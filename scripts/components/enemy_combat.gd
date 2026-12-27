class_name EnemyCombat
extends Node
## Weapon fighting for an enemy: telegraphed attacks and short combos, plus the
## reactions that give the player openings (blocked, flinch, stagger, death).
## The AI only calls start_attack(); this node runs the attack to its end.
##
## Poise: every hit chips it away. While some is left the enemy only flinches and
## keeps an attack he already started; when it runs out he staggers, whatever he
## was doing. It refills after a few seconds without being hit.

signal state_changed(new_state: State)
signal attack_started(attack: AttackData)
signal attack_landed(target: Node3D, hit: HitData)
## The player's guard caught the weapon.
signal attack_blocked(hit: HitData)
signal staggered

enum State { IDLE, WINDUP, ACTIVE, RECOVERY, RECOIL, FLINCH, STAGGER, DEAD }

@export_group("Poise")
@export var max_poise: float = 40.0
## Seconds without a hit before poise is full again.
@export var poise_reset_time: float = 3.0
@export var flinch_time: float = 0.28
## Long enough to step in and answer with a finisher.
@export var stagger_time: float = 1.6
## What is left of the stagger when he survives a finisher.
@export var finished_stagger_time: float = 0.6

@export_group("Attacking")
## Seconds the weapon is thrown back after hitting a guard that was simply held.
@export var recoil_time: float = 0.35
## The same after a timed block: wide open for a counter.
@export var parried_recoil_time: float = 1.2
## The enemy stops turning this long before the blow falls, so it can be dodged.
@export var commit_time: float = 0.18
## Peak of the lunge curve relative to the attack's lunge_speed.
@export var lunge_peak_scale: float = 1.5
## The blade glints this long before the blow falls: the cue to block or roll.
@export var tell_time: float = 0.4
@export var tell_color: Color = Color(1.0, 0.8, 0.5)
@export var tell_energy: float = 2.5

@export_group("Weapon poses (pivot rotation, degrees)")
@export var rest_pose: Vector3 = Vector3(-18.0, 0.0, -14.0)
## Held while he knows about the player: point forward.
@export var guard_pose: Vector3 = Vector3(-32.0, 10.0, 12.0)
## Held instead when the player is so close that the point would go into him.
@export var close_pose: Vector3 = Vector3(8.0, 0.0, -24.0)
## Layers the raised weapon keeps out of (world + player body).
@export_flags_3d_physics var guard_clearance_mask: int = 3
@export var recoil_pose: Vector3 = Vector3(35.0, 0.0, -35.0)
## Thrown much further back by a timed block.
@export var parried_pose: Vector3 = Vector3(70.0, 0.0, -50.0)
@export var stagger_pose: Vector3 = Vector3(20.0, 0.0, -75.0)
@export var dead_pose: Vector3 = Vector3(0.0, 0.0, -150.0)

@export_group("Weapon contact")
## The edge stays in the target this long before it is pulled free.
@export var blade_bite_time: float = 0.07
@export var blade_recoil_degrees: float = 16.0
@export var blade_recoil_time: float = 0.1
@export var blade_lift_time: float = 0.14
## The freed blade is raised leaning this far back over his shoulder.
@export var blade_lift_lean_degrees: float = 18.0

@export_group("Nodes")
@export var hitbox: HitboxComponent
## Rotating node that holds the weapon mesh.
@export var weapon_pivot: Node3D
@export var weapon_trail: SwordTrail
## Mesh that glints before a blow (optional).
@export var blade_mesh: MeshInstance3D

var state: State = State.IDLE
var current_attack: AttackData = null
var poise: float = 0.0

var _state_time: float = 0.0
var _queue: Array[AttackData] = []
## When the current stagger ends, counted from its start.
var _stagger_end: float = 0.0
## A finisher is on its way: he stays put until it lands.
var _finisher_coming: bool = false
var _was_finished: bool = false
var _since_hit: float = 0.0
var _on_guard: bool = false
var _last_hit_blocked: bool = false
var _last_hit_parried: bool = false
## The guard is currently pulled back because the player is too close.
var _guard_is_close: bool = false
var _pose_tween: Tween = null
var _blade_material: StandardMaterial3D = null


func _ready() -> void:
	poise = max_poise
	hitbox.hit_landed.connect(_on_hitbox_hit_landed)
	hitbox.blade_stopped.connect(_on_blade_stopped)
	weapon_pivot.rotation_degrees = rest_pose
	if blade_mesh != null:
		_blade_material = (blade_mesh.get_active_material(0) as StandardMaterial3D).duplicate()
		_blade_material.emission_enabled = true
		_blade_material.emission = tell_color
		_blade_material.emission_energy_multiplier = 0.0
		blade_mesh.material_override = _blade_material


# --- Called by the AI and the body ----------------------------------------------

## Starts a combo (one or more attacks in a row). Returns false when busy.
func start_attack(combo: Array[AttackData]) -> bool:
	if state != State.IDLE or combo.is_empty():
		return false
	_queue = combo.duplicate()
	_begin_next_attack()
	return true


## Weapon up (true) or carried at ease (false).
func set_on_guard(on_guard: bool) -> void:
	if on_guard == _on_guard:
		return
	_on_guard = on_guard
	if state == State.IDLE:
		_slerp_pose(_idle_pose(), 0.35)


## Applies a hit to poise. Returns true when it staggers him.
func take_poise_damage(amount: float) -> bool:
	if state == State.DEAD:
		return false
	_since_hit = 0.0
	if state == State.STAGGER:
		return false  # already reeling
	poise -= amount
	if poise <= 0.0:
		poise = max_poise
		_stagger_end = stagger_time
		_finisher_coming = false
		_was_finished = false
		_interrupt(State.STAGGER)
		_slerp_pose(stagger_pose, 0.2)
		staggered.emit()
		return true
	# A committed swing is not stopped by a light hit.
	if state != State.WINDUP and state != State.ACTIVE and state != State.RECOIL:
		_interrupt(State.FLINCH)
		_slerp_pose(_idle_pose(), 0.2)
	return false


## Reeling and open to a finisher (one per stagger).
func can_be_finished() -> bool:
	return state == State.STAGGER and not _finisher_coming and not _was_finished


## Reeling with nobody on him yet: he sways on his feet.
func is_dazed() -> bool:
	return can_be_finished()


## The hero has started a finisher: keep reeling for at least `seconds` more.
func hold_for_finisher(seconds: float) -> void:
	if state != State.STAGGER:
		return
	_finisher_coming = true
	_stagger_end = maxf(_stagger_end, _state_time + seconds)


## A finisher landed and he lived through it.
func survive_finisher() -> void:
	_finisher_coming = false
	_was_finished = true
	if state == State.STAGGER:
		_stagger_end = _state_time + finished_stagger_time


func die() -> void:
	_interrupt(State.DEAD)
	_slerp_pose(dead_pose, 0.4)


func reset() -> void:
	_interrupt(State.IDLE)
	poise = max_poise
	_on_guard = false
	_kill_pose_tween()
	weapon_pivot.rotation_degrees = rest_pose


func is_idle() -> bool:
	return state == State.IDLE


func is_attacking() -> bool:
	return state == State.WINDUP or state == State.ACTIVE or state == State.RECOVERY


## Cannot act: thrown back by a guard, hurt or dead.
func is_stunned() -> bool:
	return state == State.RECOIL or state == State.FLINCH or state == State.STAGGER or state == State.DEAD


func can_turn() -> bool:
	return state == State.IDLE or (state == State.WINDUP \
			and _state_time < current_attack.windup_time - commit_time)


## Forward step speed this frame while attacking (m/s): swells and fades like a
## real weight shift.
func get_lunge_speed() -> float:
	if current_attack == null:
		return 0.0
	var lunge_windup: float = current_attack.windup_time * current_attack.lunge_start_ratio
	var elapsed: float = -1.0
	if state == State.WINDUP:
		elapsed = _state_time - (current_attack.windup_time - lunge_windup)
	elif state == State.ACTIVE:
		elapsed = lunge_windup + _state_time
	var window: float = lunge_windup + current_attack.active_time
	if elapsed < 0.0 or window <= 0.0:
		return 0.0
	return current_attack.lunge_speed * lunge_peak_scale * sin(clampf(elapsed / window, 0.0, 1.0) * PI)


# --- State machine --------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_state_time += delta
	_since_hit += delta
	if _since_hit >= poise_reset_time:
		poise = max_poise
	_update_tell()

	match state:
		State.IDLE:
			_update_guard()
		State.WINDUP:
			if _state_time >= current_attack.windup_time:
				_enter_active()
		State.ACTIVE:
			if _state_time >= current_attack.active_time:
				_end_swing()
				_set_state(State.RECOVERY)
				_lift_and_settle(weapon_pivot.quaternion, current_attack.recovery_time)
		State.RECOVERY:
			if not _queue.is_empty() and _state_time >= current_attack.combo_window_start:
				_begin_next_attack()
			elif _state_time >= current_attack.recovery_time:
				_back_to_idle(0.0)
			elif _state_time >= blade_bite_time + blade_recoil_time + blade_lift_time:
				_update_guard()  # the sword is up and on its way down to guard
		State.RECOIL:
			if _state_time >= (parried_recoil_time if _last_hit_parried else recoil_time):
				_back_to_idle(0.3)
		State.FLINCH:
			if _state_time >= flinch_time:
				_back_to_idle(0.0)
		State.STAGGER:
			if _state_time >= _stagger_end:
				_back_to_idle(0.3)


func _begin_next_attack() -> void:
	current_attack = _queue.pop_front()
	_set_state(State.WINDUP)
	_slerp_pose(current_attack.windup_pose, current_attack.windup_time * 0.75)
	attack_started.emit(current_attack)


func _enter_active() -> void:
	_set_state(State.ACTIVE)
	_kill_pose_tween()
	weapon_pivot.rotation_degrees = current_attack.windup_pose
	_last_hit_blocked = false
	_last_hit_parried = false
	hitbox.activate(current_attack)
	if state != State.ACTIVE:
		return  # already touching the target: the blow is over
	if weapon_trail != null:
		weapon_trail.start()
	_new_pose_tween().tween_property(weapon_pivot, ^"rotation_degrees", current_attack.strike_pose,
			current_attack.active_time).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)


func _back_to_idle(pose_time: float) -> void:
	current_attack = null
	_queue.clear()
	_set_state(State.IDLE)
	if pose_time > 0.0:
		_slerp_pose(_idle_pose(), pose_time)


func _interrupt(new_state: State) -> void:
	_end_swing()
	current_attack = null
	_queue.clear()
	_set_state(new_state)


func _end_swing() -> void:
	hitbox.deactivate()
	if weapon_trail != null:
		weapon_trail.stop()


func _set_state(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	state_changed.emit(new_state)


## The blade lights up just before the blow falls.
func _update_tell() -> void:
	if _blade_material == null:
		return
	var glow: float = 0.0
	if state == State.WINDUP:
		var left: float = current_attack.windup_time - _state_time
		var waiting: float = clampf(left / maxf(tell_time, 0.01), 0.0, 1.0)
		glow = 1.0 - waiting * waiting  # flares up quickly, so it reads from the start
	_blade_material.emission_energy_multiplier = glow * tell_energy


# --- Dealing hits ---------------------------------------------------------------

func _on_hitbox_hit_landed(hurtbox: HurtboxComponent, hit: HitData) -> void:
	_last_hit_blocked = hit.blocked
	_last_hit_parried = hit.parried
	var target: Node3D = hurtbox.owner as Node3D
	if hit.blocked:
		attack_blocked.emit(hit)
		return
	HitStop.freeze(hit.attack.hit_stop_time)
	attack_landed.emit(target, hit)
	Events.hit_landed.emit(hit.attacker, target, hit.damage)


## The weapon met the player: it never passes through. Against a raised guard it
## is thrown back and leaves the enemy open; otherwise it bites and is pulled free.
func _on_blade_stopped(contact_rotation_degrees: Vector3, _contact_point: Vector3) -> void:
	if state != State.ACTIVE:
		return
	_kill_pose_tween()
	weapon_pivot.rotation_degrees = contact_rotation_degrees
	var attack: AttackData = current_attack
	_end_swing()
	if _last_hit_blocked:
		_queue.clear()
		_set_state(State.RECOIL)
		_slerp_pose(parried_pose if _last_hit_parried else recoil_pose, 0.22, Tween.EASE_OUT)
		return

	_set_state(State.RECOVERY)
	var arc: Vector3 = (attack.strike_pose - attack.windup_pose).normalized()
	var recoil: Vector3 = contact_rotation_degrees - arc * blade_recoil_degrees
	var tween: Tween = _new_pose_tween()
	tween.tween_interval(blade_bite_time)
	tween.tween_property(weapon_pivot, ^"rotation_degrees", recoil, blade_recoil_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_append_lift(tween, _quat_of(recoil), attack.recovery_time - blade_bite_time - blade_recoil_time)


# --- Weapon poses ---------------------------------------------------------------

func _idle_pose() -> Vector3:
	if not _on_guard:
		return rest_pose
	_guard_is_close = not hitbox.is_blade_clear(guard_pose, guard_clearance_mask)
	return close_pose if _guard_is_close else guard_pose


## Pulls the weapon back when the player walks into its point, and lowers it again.
func _update_guard() -> void:
	if not _on_guard:
		return
	# On its way to a guard that is no longer free: turn it aside at once.
	if _pose_tween != null and _pose_tween.is_running() and _guard_is_close:
		return
	if _guard_is_close == hitbox.is_blade_clear(guard_pose, guard_clearance_mask):
		_slerp_pose(_idle_pose(), 0.15)


func _lift_and_settle(from: Quaternion, total_time: float) -> void:
	_append_lift(_new_pose_tween(), from, total_time)


## Pulls the blade up and slightly back, out of whatever is in front, then on guard.
func _append_lift(tween: Tween, from: Quaternion, total_time: float) -> void:
	var lifted: Quaternion = from
	var blade_direction: Vector3 = (from * Vector3.UP).normalized()
	var clear_direction: Vector3 = Vector3(0.0, 1.0, tan(deg_to_rad(blade_lift_lean_degrees))).normalized()
	if blade_direction.dot(clear_direction) > -0.95:
		lifted = (Quaternion(blade_direction, clear_direction) * from).normalized()
	_append_slerp(tween, from, lifted, blade_lift_time, Tween.EASE_IN_OUT)
	_append_slerp(tween, lifted, _quat_of(_idle_pose()), maxf(total_time - blade_lift_time, 0.15), Tween.EASE_IN_OUT)


func _slerp_pose(target: Vector3, duration: float, ease_type: Tween.EaseType = Tween.EASE_IN_OUT) -> void:
	_append_slerp(_new_pose_tween(), weapon_pivot.quaternion, _quat_of(target), duration, ease_type)


## Appends a rotation along the shortest path to `tween`.
func _append_slerp(tween: Tween, from: Quaternion, to: Quaternion, duration: float,
		ease_type: Tween.EaseType) -> void:
	tween.tween_method(func(weight: float) -> void:
		weapon_pivot.quaternion = from.slerp(to, weight),
		0.0, 1.0, maxf(duration, 0.01)).set_trans(Tween.TRANS_CUBIC).set_ease(ease_type)


func _quat_of(rotation_deg: Vector3) -> Quaternion:
	var radians: Vector3 = Vector3(deg_to_rad(rotation_deg.x), deg_to_rad(rotation_deg.y), deg_to_rad(rotation_deg.z))
	return Basis.from_euler(radians, weapon_pivot.rotation_order).get_rotation_quaternion()


func _kill_pose_tween() -> void:
	if _pose_tween != null and _pose_tween.is_valid():
		_pose_tween.kill()


func _new_pose_tween() -> Tween:
	_kill_pose_tween()
	_pose_tween = create_tween()
	_pose_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	return _pose_tween
