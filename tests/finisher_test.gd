extends SceneTree
## Checks the finisher: when it is offered, that the hero steps to the right place,
## that it lands from every distance without cutting through, and how it ends. Run:
##   godot --headless --path . --fixed-fps 60 --script res://tests/finisher_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const SPOT: Vector3 = Vector3(8, 0, 8)

var main
var player
var hero
var bandit
var enemy
var fails: int = 0


func _initialize() -> void:
	seed(7)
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


func wait_until(condition: Callable, max_frames: int = 240) -> bool:
	for i in max_frames:
		if condition.call():
			return true
		await physics_frame
	return false


func tap(action: StringName) -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await physics_frame


## Both on the spot, full health, facing each other `distance` apart. The bandit does not think.
func place(distance: float) -> void:
	await wait_until(func(): return hero.state == hero.State.IDLE and not player.is_dodging() and not player.is_recovering())
	Engine.time_scale = 1.0
	player.global_position = SPOT
	player.velocity = Vector3.ZERO
	player.knockback.clear()
	player.visual.rotation.y = PI  # looks along +Z
	player.stamina.current_stamina = player.stamina.max_stamina
	player.health.revive()
	bandit.brain.active = false
	bandit.perception.set_physics_process(false)
	bandit.combat.reset()
	bandit.global_position = SPOT + Vector3(0, 0, distance)
	bandit.velocity = Vector3.ZERO
	bandit.knockback.clear()
	bandit.health.revive()
	bandit.visual.rotation.y = -bandit.global_rotation.y
	await frames(3)


func clearance(hitbox, body) -> float:
	var seg: PackedVector3Array = hitbox.get_blade_segment()
	var core: PackedVector3Array = body.get_node("%Hurtbox").get_core_segment()
	var radius: float = body.get_node("%Hurtbox").get_surface_radius()
	var best: float = INF
	for i in 41:
		var p: Vector3 = seg[0].lerp(seg[1], float(i) / 40.0)
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, core[0], core[1])) - radius)
	return best


## Makes the bandit reel without moving him.
func stagger_him() -> void:
	enemy.take_poise_damage(100.0)
	await frames(8)


## Follows a finisher to its end. Returns what the blade did.
func follow(max_frames: int = 150) -> Dictionary:
	var before: float = bandit.health.current_health
	var result: Dictionary = {"closest": INF, "gap": 0.0, "damage": 0.0, "reeling": false, "worst": ""}
	for i in max_frames:
		var state_before = enemy.state
		await physics_frame
		if result["damage"] == 0.0 and bandit.health.current_health < before:
			result["damage"] = before - bandit.health.current_health
			result["gap"] = bandit.distance_to(player.global_position)
			result["reeling"] = state_before == enemy.State.STAGGER
		if not bandit.health.is_dead():
			var c: float = clearance(player.get_node("%Hitbox"), bandit)
			if c < result["closest"]:
				result["closest"] = c
				result["worst"] = "f%d %s" % [i, hero.State.keys()[hero.state]]
		if hero.state == hero.State.IDLE and i > 5:
			break
	return result


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	hero = player.combat
	bandit = main.get_node("Enemies/Bandit")
	enemy = bandit.combat
	for dummy in main.get_node("Dummies").get_children():
		dummy.global_position += Vector3(-15, 0, -8)
	var S = hero.State
	var ES = enemy.State
	var finder = player.get_node("%FinisherComponent")
	var prompt = finder.get_node("Prompt")
	var pcam = player.camera.pcam

	# --- When it is offered ------------------------------------------------------------
	await place(1.8)
	check("not_offered_on_a_steady_enemy", finder.find_target() == null and not prompt.visible)
	await tap(&"attack_heavy")
	await wait_until(func(): return hero.is_attacking(), 20)
	check("heavy_stays_heavy", hero.current_attack.id == &"heavy")
	await place(1.8)
	await stagger_him()
	check("offered_on_a_reeling_enemy", finder.find_target() == bandit and prompt.visible)
	check("he_sways", bandit.body_motion.dazed)
	player.visual.rotation.y = 0.0
	await frames(2)
	check("not_offered_behind_the_back", finder.find_target() == null and not prompt.visible)
	await place(4.5)
	await stagger_him()
	check("not_offered_from_afar", finder.find_target() == null)
	await place(3.0)
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	wall_shape.shape = BoxShape3D.new()
	wall_shape.shape.size = Vector3(3, 3, 0.2)
	wall.add_child(wall_shape)
	main.add_child(wall)
	wall.global_position = SPOT + Vector3(0, 1.5, 1.5)
	await stagger_him()
	check("not_offered_through_a_wall", finder.find_target() == null)
	wall.free()

	# --- From every distance, with no stamina left ----------------------------------------
	for distance: float in [0.85, 1.2, 1.6, 2.4, 3.4]:
		await place(distance)
		bandit.health.max_health = 300.0
		bandit.health.revive()
		await stagger_him()
		player.stamina.current_stamina = 0.0
		await tap(&"attack_heavy")
		await wait_until(func(): return hero.is_attacking(), 20)
		check("%.1fm_starts" % distance, hero.is_finishing() and hero.finisher_target == bandit)
		check("%.1fm_prompt_goes_away" % distance, not finder.prompt.visible or finder.find_target() == null)
		var r: Dictionary = await follow()
		check("%.1fm_lands_while_he_reels" % distance, is_equal_approx(r["damage"], 90.0) and r["reeling"], str(r))
		check("%.1fm_stands_at_the_right_distance" % distance, absf(r["gap"] - hero.finisher_distance) < 0.3, "gap %.2f" % r["gap"])
		check("%.1fm_never_cuts_through" % distance, r["closest"] > 0.015, "closest %.3f (%s)" % [r["closest"], r["worst"]])

	# --- From the side: the hero turns to him -----------------------------------------------
	await place(1.8)
	player.visual.rotation.y = PI + deg_to_rad(65.0)
	await stagger_him()
	await tap(&"attack_heavy")
	var side: Dictionary = await follow()
	check("turns_to_a_target_at_the_side", is_equal_approx(side["damage"], 90.0), str(side))

	# --- At the last moment -------------------------------------------------------------------
	await place(2.4)
	enemy.take_poise_damage(100.0)
	await frames(roundi(enemy.stagger_time * 60.0) - 5)
	await tap(&"attack_heavy")
	var late: Dictionary = await follow()
	check("late_press_still_lands", is_equal_approx(late["damage"], 90.0) and late["reeling"], str(late))

	# --- He lives through it ----------------------------------------------------------------------
	await place(1.6)
	await stagger_him()
	await tap(&"attack_heavy")
	await wait_until(func(): return bandit.health.current_health < 300.0, 90)
	check("only_one_finisher_per_stagger", enemy.state == ES.STAGGER and not enemy.can_be_finished())
	await wait_until(func(): return Engine.time_scale > 0.9, 60)
	var left: Array = [0]
	await wait_until(func():
		left[0] += 1
		return enemy.state != ES.STAGGER, 120)
	check("survivor_recovers_soon", left[0] > 20 and left[0] < 45, "%d frames" % left[0])
	await place(1.6)
	await stagger_him()
	check("offered_again_next_time", enemy.can_be_finished())

	# --- Heavy blows do not stop it, death does -----------------------------------------------------
	await tap(&"attack_heavy")
	await frames(10)
	var hit := HitData.new()
	hit.attacker = bandit
	hit.damage = 32.0
	hit.poise_damage = 32.0
	player.get_node("%Hurtbox").receive_hit(hit)
	check("holds_through_a_heavy_blow", hero.is_finishing() and is_equal_approx(player.health.current_health, 118.0))
	await wait_until(func(): return hero.state == S.IDLE)

	# --- Camera --------------------------------------------------------------------------------------
	await place(1.6)
	await frames(60)
	var normal: float = pcam.get_spring_length()
	await stagger_him()
	await tap(&"attack_heavy")
	await wait_until(func(): return hero.state == S.ACTIVE, 90)
	var close: float = pcam.get_spring_length()
	await wait_until(func(): return hero.state == S.IDLE)
	await frames(90)
	check("camera_moves_in_and_back", close < normal * 0.85 and absf(pcam.get_spring_length() - normal) < 0.05 and absf(normal - 4.5) < 0.05,
			"%.2f -> %.2f -> %.2f" % [normal, close, pcam.get_spring_length()])

	# --- Real fights, start to end ---------------------------------------------------------------------
	bandit.health.max_health = 120.0
	await place(1.7)
	Input.action_press(&"attack_heavy")
	hero.request_attack(&"heavy")
	await wait_until(func(): return bandit.health.current_health < 120.0, 180)
	Input.action_release(&"attack_heavy")
	await wait_until(func(): return hero.state == S.IDLE)
	var thrown: float = bandit.distance_to(player.global_position)
	Input.action_press(&"move_forward")
	player.lock_on._set_target(bandit)
	var offered: bool = await wait_until(func(): return finder.prompt.visible, 90)
	await tap(&"attack_heavy")
	Input.action_release(&"move_forward")
	await follow()
	check("charged_heavy_then_finisher_kills", offered and bandit.health.is_dead(),
			"thrown %.2f m, hp %.0f" % [thrown, bandit.health.current_health])
	check("no_prompt_over_a_corpse", not prompt.visible)
	player.lock_on.release()

	await place(1.7)
	bandit._set_alive(true)
	bandit.body_motion.stand_up()
	bandit.add_to_group(&"lock_on_target")
	await place(1.7)
	for i in 3:
		var before: float = bandit.health.current_health
		hero.request_attack(&"light")
		await wait_until(func(): return bandit.health.current_health < before)
	await frames(12)
	await tap(&"attack_heavy")
	await wait_until(func(): return hero.is_finishing(), 60)
	var combo: Dictionary = await follow()
	check("combo_flows_into_the_finisher", bandit.health.is_dead(), str(combo))
	check("combo_finisher_never_cuts_through", combo["closest"] > 0.015, "%.3f %s" % [combo["closest"], combo["worst"]])

	# --- Hero dies in the middle: the bandit gets away --------------------------------------------------------
	bandit._set_alive(true)
	bandit.body_motion.stand_up()
	bandit.add_to_group(&"lock_on_target")
	await place(2.0)
	await stagger_him()
	await tap(&"attack_heavy")
	await frames(6)
	player.health.take_damage(1000.0)
	check("he_recovers_when_the_hero_dies", await wait_until(func(): return enemy.state == ES.IDLE, 150)
			and is_equal_approx(bandit.health.current_health, 120.0))

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
