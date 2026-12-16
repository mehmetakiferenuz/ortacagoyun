extends SceneTree
## Headless test for the "weight and feel" layer: heavy acceleration, body lean,
## roll / backstep, winded state, charged heavy attack, running attack, sword
## trail and hit effects. Run:
##   godot --headless --path . --script res://tests/feel_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

var main
var player
var combat
var motion
var dummy
var fails: int = 0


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


func tap(action: StringName) -> void:
	hold(action)
	await physics_frame
	release(action)


func hold(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)


func release(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = false
	Input.parse_input_event(ev)


func wait_until(cond: Callable, max_frames: int = 240) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await physics_frame
	return false


func reset(pos: Vector3 = Vector3(10, 0, 4)) -> void:
	# Let released inputs settle first, then put the hero back.
	await frames(2)
	# Away from the dummies unless a test puts us in front of one.
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.visual.rotation.y = 0.0
	player.knockback.clear()
	player.stamina.current_stamina = player.stamina.max_stamina
	player.health.revive()
	await frames(10)


func count_effects(scene_path: String) -> int:
	var n: int = 0
	for child in root.get_children():
		if child.scene_file_path == scene_path and not child.is_queued_for_deletion():
			n += 1
	return n


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	combat = player.combat
	motion = player.body_motion
	dummy = main.get_node("Dummies/TrainingDummy")
	var S = combat.State

	# --- Weighty acceleration and lean --------------------------------------
	await reset()
	hold(&"move_forward")
	await frames(3)
	var early_speed: float = player.get_horizontal_speed()
	var lean_start: float = motion.get_lean_degrees().x
	check("starts_gradually", early_speed < player.walk_speed * 0.6, "speed after 3 frames=%.2f" % early_speed)
	check("leans_into_start", lean_start < -1.0, "pitch=%.1f" % lean_start)
	hold(&"sprint")
	await frames(10)
	var mid_sprint: float = player.get_horizontal_speed()
	await frames(50)
	var full_sprint: float = player.get_horizontal_speed()
	check("sprint_builds_up", mid_sprint < full_sprint - 0.5 and full_sprint > player.sprint_speed * 0.95,
			"after 10f=%.2f after 60f=%.2f" % [mid_sprint, full_sprint])
	check("runs_leaning_forward", motion.get_lean_degrees().x < -4.0, "pitch=%.1f" % motion.get_lean_degrees().x)
	check("step_bob", motion.position.y > 0.0 or motion._bob_phase > 1.0, "bob=%.3f" % motion.position.y)

	# Hard turn at full sprint: wide arc, the body banks into it.
	release(&"move_forward")
	hold(&"move_right")
	var max_bank: float = 0.0
	for i in 12:
		await physics_frame
		max_bank = maxf(max_bank, absf(motion.get_lean_degrees().y))
	var facing = player.get_facing()
	check("wide_turn_at_sprint", facing.dot(Vector3.RIGHT) < 0.95, "facing=%s" % facing)
	check("banks_into_turn", max_bank > 2.0, "bank=%.1f" % max_bank)
	release(&"move_right")
	release(&"sprint")

	# Letting go: he brakes over a few frames and leans back.
	await frames(4)
	check("brakes_with_lean_back", motion.get_lean_degrees().x > -3.0, "pitch=%.1f" % motion.get_lean_degrees().x)
	await frames(40)
	check("comes_to_rest", player.get_horizontal_speed() < 0.1, "speed=%.2f" % player.get_horizontal_speed())

	# --- Running attack -----------------------------------------------------
	await reset(Vector3(0, 0, 3))
	hold(&"move_forward")
	hold(&"sprint")
	var running: bool = await wait_until(func() -> bool: return player.is_sprinting(), 120)
	await frames(15)
	await tap(&"attack_light")
	await frames(2)
	release(&"move_forward")
	release(&"sprint")
	check("sprint_attack_used", running and combat.current_attack == combat.sprint_attack,
			"attack=%s" % (combat.current_attack.id if combat.current_attack else "none"))
	await wait_until(func() -> bool: return combat.state == S.IDLE, 120)

	# --- Charged heavy attack ------------------------------------------------
	dummy.health.max_health = 300.0  # so a charged blow is not capped by low health
	dummy.health.revive()
	await reset(Vector3(0, 0, -4.3))
	dummy.global_position = Vector3(0, 0, -6)
	dummy.knockback.clear()
	var powers: Array = []
	combat.charge_released.connect(func(p: float) -> void: powers.append(p))
	var hp_before: float = dummy.health.current_health
	hold(&"attack_heavy")
	var charged: bool = await wait_until(func() -> bool: return combat.is_charging(), 90)
	check("heavy_enters_charge", charged, "state=%d" % combat.state)
	var pose_a: Vector3 = player.get_node("%SwordPivot").rotation_degrees
	await frames(20)
	var pose_b: Vector3 = player.get_node("%SwordPivot").rotation_degrees
	check("charge_trembles", pose_a != pose_b, "")
	await frames(40)  # full charge auto-releases at max_charge_time (0.8 s)
	release(&"attack_heavy")
	await wait_until(func() -> bool: return combat.state == S.RECOVERY, 120)
	var full_damage: float = hp_before - dummy.health.current_health
	check("charge_released_at_full_power", not powers.is_empty() and powers[0] > 1.5, "powers=%s" % [powers])
	check("charged_hit_harder", full_damage > combat.heavy_attack.damage * 1.4, "damage=%.1f" % full_damage)
	await wait_until(func() -> bool: return combat.state == S.IDLE, 120)

	# Quick release: no charge, normal damage.
	dummy.health.revive()
	await reset(Vector3(0, 0, -4.3))
	dummy.global_position = Vector3(0, 0, -6)
	dummy.knockback.clear()
	powers.clear()
	hp_before = dummy.health.current_health
	await tap(&"attack_heavy")
	await wait_until(func() -> bool: return combat.state == S.RECOVERY, 120)
	var tap_damage: float = hp_before - dummy.health.current_health
	check("tap_heavy_not_charged", powers.is_empty() and absf(tap_damage - combat.heavy_attack.damage) < 0.5,
			"damage=%.1f" % tap_damage)
	await wait_until(func() -> bool: return combat.state == S.IDLE, 120)

	# --- Sword trail and impact effect --------------------------------------
	dummy.health.revive()
	await reset(Vector3(0, 0, -4.3))
	dummy.global_position = Vector3(0, 0, -6)
	dummy.knockback.clear()
	var trail = player.get_node("%SwordTrail")
	await frames(90)  # let earlier debris clear
	const STRAW := "res://assets/vfx/straw_hit.tscn"
	var effects_before: int = count_effects(STRAW)
	await tap(&"attack_light")
	await wait_until(func() -> bool: return combat.state == S.ACTIVE, 60)
	await frames(2)
	check("trail_emits_during_swing", trail.is_emitting() and trail.get_sample_count() >= 2,
			"samples=%d" % trail.get_sample_count())
	await wait_until(func() -> bool: return combat.state == S.RECOVERY, 60)
	await frames(1)
	check("impact_effect_spawned", count_effects(STRAW) > effects_before, "%d -> %d" % [effects_before, count_effects(STRAW)])
	check("trail_stops_after_swing", not trail.is_emitting(), "")
	await frames(30)
	check("trail_fades_out", trail.get_sample_count() == 0, "samples=%d" % trail.get_sample_count())
	await wait_until(func() -> bool: return combat.state == S.IDLE, 120)
	await frames(90)
	check("impact_effect_cleans_up", count_effects(STRAW) == 0, "left=%d" % count_effects(STRAW))

	# --- Roll: fast start, slows down, tumbles, short get-up -----------------
	await reset()
	hold(&"move_right")
	await frames(2)
	await tap(&"dodge")
	await frames(2)
	var roll_start_speed: float = player.get_horizontal_speed()
	check("roll_turns_body", player.get_facing().dot(Vector3.RIGHT) > 0.95, "facing=%s" % player.get_facing())
	check("roll_tumbles", motion.is_rolling(), "")
	await frames(10)
	var tumble_up: Vector3 = motion.global_basis.y
	check("body_upside_down_mid_roll", tumble_up.dot(Vector3.UP) < 0.3, "up=%s" % tumble_up)
	await wait_until(func() -> bool: return not player.is_dodging(), 60)
	var roll_end_speed: float = player.get_horizontal_speed()
	check("roll_loses_momentum", roll_end_speed < roll_start_speed * 0.6,
			"start=%.2f end=%.2f" % [roll_start_speed, roll_end_speed])
	check("get_up_after_roll", player.is_recovering(), "")
	await frames(20)
	release(&"move_right")
	check("upright_after_roll", motion.global_basis.y.dot(Vector3.UP) > 0.97, "up=%s" % motion.global_basis.y)

	# Backstep: no input, hops back without turning around.
	await reset()
	var start_z: float = player.global_position.z
	await tap(&"dodge")
	await wait_until(func() -> bool: return not player.is_dodging(), 60)
	check("backstep_keeps_facing", player.get_facing().dot(Vector3.FORWARD) > 0.99, "facing=%s" % player.get_facing())
	var hop: float = player.global_position.z - start_z
	check("backstep_moves_back", hop > 1.0 and hop < 3.5, "hop=%.2f" % hop)

	# --- Running out of stamina: winded ---------------------------------------
	await reset()
	player.stamina.current_stamina = 3.0
	hold(&"move_forward")
	hold(&"sprint")
	var got_winded: bool = await wait_until(func() -> bool: return player.is_winded(), 60)
	check("winded_when_empty", got_winded, "")
	await frames(30)
	check("winded_moves_slowly", player.get_horizontal_speed() < player.walk_speed * 0.75,
			"speed=%.2f" % player.get_horizontal_speed())
	release(&"sprint")
	release(&"move_forward")
	await frames(60)
	check("winded_recovers", not player.is_winded(), "")

	# --- Block spark -----------------------------------------------------------
	await reset(Vector3(0, 0, 4))
	const SPARK := "res://assets/vfx/sword_spark.tscn"
	var sparks_before: int = count_effects(SPARK)
	hold(&"block")
	await frames(5)
	var hit = HitData.new()
	hit.damage = 10.0
	hit.attacker = dummy
	hit.knockback = Vector3.ZERO
	dummy.global_position = Vector3(0, 0, 2.5)
	player.get_node("Hurtbox").receive_hit(hit)
	await frames(1)
	check("block_spark_spawned", count_effects(SPARK) > sparks_before, "")
	release(&"block")
	dummy.global_position = Vector3(0, 0, -6)

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
