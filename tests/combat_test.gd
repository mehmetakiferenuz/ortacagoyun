extends SceneTree
## Headless combat test. Run:
##   godot --headless --path . --script res://tests/combat_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

var main
var player
var combat
var dummy
var fails: int = 0
var hits_seen: int = 0
var time_scale_at_hit: float = 1.0


func _initialize() -> void:
	main = load("res://scenes/world/main.tscn").instantiate()
	root.add_child(main)
	_run()


func check(name: String, ok: bool, info: String = "") -> void:
	if not ok:
		fails += 1
	print(("PASS " if ok else "FAIL ") + name + "  " + info)


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await physics_frame
	ev = InputEventAction.new()
	ev.action = action
	ev.pressed = false
	Input.parse_input_event(ev)


func wait_state(state: int, max_frames: int = 240) -> bool:
	for i in max_frames:
		if combat.state == state:
			return true
		await physics_frame
	return false


func reset_positions() -> void:
	# Hero 1.7 m in front of the first dummy, facing it (-Z).
	player.global_position = Vector3(0, 0, -4.3)
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	player.knockback.clear()
	dummy.global_position = Vector3(0, 0, -6)
	dummy.knockback.clear()
	player.stamina.current_stamina = player.stamina.max_stamina
	player.health.revive()


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	combat = player.combat
	dummy = main.get_node("Dummies/TrainingDummy")
	combat.attack_hit.connect(func(_t, _h):
		hits_seen += 1
		time_scale_at_hit = Engine.time_scale)
	var S = combat.State

	# --- Light attack lands --------------------------------------------------
	reset_positions()
	await frames(5)
	var pose_before: Vector3 = player.get_node("%SwordPivot").rotation_degrees
	await press(&"attack_light")
	await frames(1)
	check("light_starts_windup", combat.state == S.WINDUP and combat.current_attack.id == &"light_1")
	check("light_costs_stamina", is_equal_approx(player.stamina.current_stamina, 86.0), "st=%.1f" % player.stamina.current_stamina)
	check("no_free_movement_while_attacking", not combat.can_move())
	await wait_state(S.ACTIVE)
	await wait_state(S.RECOVERY)
	check("light_hits_dummy", is_equal_approx(dummy.health.current_health, 42.0), "hp=%.1f" % dummy.health.current_health)
	check("hit_stop_triggered", time_scale_at_hit < 0.5, "time_scale=%.2f" % time_scale_at_hit)
	check("camera_shake", player.get_node("CameraShake").is_emitting())
	check("sword_swung", player.get_node("%SwordPivot").rotation_degrees.distance_to(pose_before) > 30.0)
	await frames(10)  # past the hit-stop
	# Pushed away from the hero, and a little along the direction of the cut.
	var moved: Vector3 = dummy.global_position - Vector3(0, 0, -6)
	moved.y = 0.0
	check("dummy_knocked_back", moved.length() > 0.1 and moved.z < -0.03, "moved=%s" % moved)
	check("hero_lunged_forward", player.global_position.z < -4.35, "z=%.2f" % player.global_position.z)
	check("one_hit_per_swing", hits_seen == 1, "hits=%d" % hits_seen)

	# --- Combo chain ----------------------------------------------------------
	await press(&"attack_light")  # queued during recovery -> light_2
	await wait_state(S.WINDUP)
	check("combo_second_hit", combat.current_attack != null and combat.current_attack.id == &"light_2")
	await wait_state(S.RECOVERY)
	await press(&"attack_light")
	await wait_state(S.WINDUP)
	check("combo_third_hit", combat.current_attack != null and combat.current_attack.id == &"light_3")
	await wait_state(S.RECOVERY)
	check("dummy_destroyed_by_combo", dummy.health.is_dead() and not dummy.visible, "hp=%.1f hits=%d" % [dummy.health.current_health, hits_seen])
	await wait_state(S.IDLE, 120)
	check("back_to_idle", combat.state == S.IDLE)

	# --- Dummy respawns -------------------------------------------------------
	await create_timer(3.3).timeout
	check("dummy_respawned", dummy.visible and is_equal_approx(dummy.health.current_health, 60.0) and dummy.is_in_group(&"lock_on_target"))

	# --- Heavy attack ----------------------------------------------------------
	reset_positions()
	await frames(5)
	await press(&"attack_heavy")
	await frames(1)
	check("heavy_starts", combat.current_attack != null and combat.current_attack.id == &"heavy")
	await create_timer(0.45).timeout
	check("heavy_slow_windup", combat.state == S.WINDUP, "state=%d" % combat.state)
	await wait_state(S.RECOVERY)
	check("heavy_damage", is_equal_approx(dummy.health.current_health, 15.0), "hp=%.1f" % dummy.health.current_health)
	await frames(30)  # the hit now lands at contact, so the freeze is still running at RECOVERY
	check("heavy_pushes_far", dummy.global_position.z < -6.8, "z=%.2f" % dummy.global_position.z)
	await wait_state(S.IDLE, 120)

	# --- Not enough stamina ------------------------------------------------------
	reset_positions()
	player.stamina.current_stamina = 5.0
	await press(&"attack_light")
	await frames(3)
	check("no_attack_without_stamina", combat.state == S.IDLE and combat.current_attack == null)

	# --- Roll cancels recovery -----------------------------------------------------
	reset_positions()
	await press(&"attack_light")
	await wait_state(S.RECOVERY)
	await press(&"dodge")
	check("dodge_waits_for_the_swing", not player.is_dodging())
	for i in 40:
		if player.is_dodging():
			break
		await physics_frame
	check("dodge_cancels_recovery", player.is_dodging() and combat.state == S.IDLE)
	var hit := HitData.new()
	hit.attacker = dummy
	hit.damage = 30.0
	hit.poise_damage = 30.0
	check("dodge_iframes_ignore_hit", not player.get_node("%Hurtbox").receive_hit(hit))
	await frames(40)

	# --- Block from the front --------------------------------------------------------
	reset_positions()
	Input.action_press(&"block")
	await frames(16)  # a held guard, past the timed-block window
	check("blocking", combat.is_blocking())
	hit = HitData.new()
	hit.attacker = dummy
	hit.damage = 30.0
	hit.poise_damage = 30.0
	hit.knockback = Vector3(0, 0, 3)
	player.get_node("%Hurtbox").receive_hit(hit)
	check("block_reduces_damage", is_equal_approx(player.health.current_health, 145.5), "hp=%.1f" % player.health.current_health)
	check("block_costs_stamina", is_equal_approx(player.stamina.current_stamina, 67.0), "st=%.1f" % player.stamina.current_stamina)
	check("still_blocking_after_hit", combat.is_blocking())

	# --- Guard break ----------------------------------------------------------------
	player.stamina.current_stamina = 10.0
	player.get_node("%Hurtbox").receive_hit(hit)
	check("guard_break", combat.state == S.GUARD_BROKEN and player.stamina.current_stamina <= 0.01, "state=%d" % combat.state)
	await press(&"attack_light")
	await frames(3)
	check("no_attack_while_guard_broken", combat.state == S.GUARD_BROKEN)
	await wait_state(S.IDLE, 120)

	# --- Hit from behind ignores the block --------------------------------------------
	reset_positions()
	await frames(3)
	var behind := Node3D.new()
	main.add_child(behind)
	behind.global_position = player.global_position + Vector3(0, 0, 3)
	hit = HitData.new()
	hit.attacker = behind
	hit.damage = 30.0
	hit.poise_damage = 30.0
	player.get_node("%Hurtbox").receive_hit(hit)
	check("block_fails_from_behind", is_equal_approx(player.health.current_health, 120.0) and combat.state == S.STAGGER, "hp=%.1f state=%d" % [player.health.current_health, combat.state])
	Input.action_release(&"block")
	await wait_state(S.IDLE, 120)

	# --- Stagger interrupts an attack ----------------------------------------------------
	reset_positions()
	await press(&"attack_heavy")
	await frames(5)
	hit = HitData.new()
	hit.attacker = dummy
	hit.damage = 10.0
	hit.poise_damage = 10.0
	player.get_node("%Hurtbox").receive_hit(hit)
	check("stagger_interrupts_attack", combat.state == S.STAGGER and not player.get_node("%Hitbox").is_active())

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
