extends SceneTree
## Checks the first bandit: senses, movement, attacks, reactions, death and a
## longer free fight driven by his behavior tree. Run (--fixed-fps = as fast as it can):
##   godot --headless --path . --fixed-fps 60 --script res://tests/bandit_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const HERO_RADIUS: float = 0.45
const BLADE_RADIUS: float = 0.05

var main
var player
var bandit
var combat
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


func wait_until(condition: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if condition.call():
			return true
		await physics_frame
	return false


func yaw_to(from: Vector3, to: Vector3) -> float:
	return atan2(-(to.x - from.x), -(to.z - from.z))


## Puts both on the spot with full health; the bandit looks along `bandit_look`.
func place(hero_pos: Vector3, bandit_pos: Vector3, bandit_look: Vector3, thinking: bool) -> void:
	Engine.time_scale = 1.0
	player.combat.cancel_attack()
	player.global_position = hero_pos
	player.velocity = Vector3.ZERO
	player.knockback.clear()
	player.visual.rotation.y = yaw_to(hero_pos, bandit_pos)
	player.stamina.current_stamina = player.stamina.max_stamina
	player.health.revive()
	bandit.brain.active = false
	bandit.perception.set_physics_process(false)
	bandit.perception.forget()
	bandit.combat.reset()
	bandit.needs_space = false
	bandit.global_position = bandit_pos
	bandit.velocity = Vector3.ZERO
	bandit.knockback.clear()
	bandit.health.revive()
	bandit.visual.rotation.y = yaw_to(Vector3.ZERO, bandit_look) - bandit.global_rotation.y
	bandit.home = Transform3D(bandit.global_basis, bandit_pos)
	await frames(3)
	bandit.brain.active = thinking
	bandit.perception.set_physics_process(thinking)


func hero_clearance() -> float:
	var seg: PackedVector3Array = bandit.get_node("%Hitbox").get_blade_segment()
	var a: Vector3 = player.global_position + Vector3(0, HERO_RADIUS, 0)
	var b: Vector3 = player.global_position + Vector3(0, 2.0 - HERO_RADIUS, 0)
	var best: float = INF
	for i in 41:
		var p: Vector3 = seg[0].lerp(seg[1], float(i) / 40.0)
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)) - HERO_RADIUS)
	return best


func hit_on(target, attacker, damage: float, push: Vector3 = Vector3.ZERO, poise_damage: float = damage):
	var hit := HitData.new()
	hit.attacker = attacker
	hit.damage = damage
	hit.poise_damage = poise_damage
	hit.knockback = push
	return target.get_node("%Hurtbox").receive_hit(hit)


## One combo, started by hand. Returns what happened.
func swing(attacks: Array) -> Dictionary:
	var typed: Array[AttackData] = []
	for attack in attacks:
		typed.append(attack)
	var before: float = player.health.current_health
	var closest: float = INF
	var worst: String = ""
	combat.start_attack(typed)
	for i in 400:
		await physics_frame
		if combat.state != combat.State.IDLE and combat.state != combat.State.WINDUP or i > 45:
			var c: float = hero_clearance()
			if c < closest:
				closest = c
				worst = "%s t=%.2f" % [combat.State.keys()[combat.state], combat._state_time]
		if combat.state == combat.State.IDLE:
			break
	return {"damage": before - player.health.current_health, "closest": closest, "worst": worst}


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	bandit = main.get_node("Enemies/Bandit")
	combat = bandit.combat
	for dummy in main.get_node("Dummies").get_children():
		dummy.global_position += Vector3(-15, 0, -8)
	var S = combat.State
	var attack_path: String = "res://scenes/enemies/bandit/attacks/%s.tres"
	var slash = load(attack_path % "slash")
	var backslash = load(attack_path % "backslash")
	var chop = load(attack_path % "chop")

	check("calm_at_start", bandit.get_target() == null and combat.state == S.IDLE)
	check("navigation_baked", main.get_node("NavigationRegion3D").navigation_mesh.get_polygon_count() > 0)

	# --- Senses -----------------------------------------------------------------
	var spot: Vector3 = Vector3(8, 0, 8)
	await place(spot + Vector3(0, 0, 6), spot, Vector3(0, 0, -1), true)
	bandit.brain.active = false  # keep him looking away
	await frames(60)
	check("unseen_behind_his_back", bandit.get_target() == null)
	await place(spot + Vector3(0, 0, 2.2), spot, Vector3(0, 0, -1), true)
	check("hears_someone_right_behind", await wait_until(func(): return bandit.get_target() != null, 30))
	await place(spot + Vector3(0, 0, 16), spot, Vector3(0, 0, 1), true)
	await frames(60)
	check("too_far_to_see", bandit.get_target() == null)
	await place(Vector3(-6, 0, -7), Vector3(-6, 0, 0), Vector3(0, 0, -1), true)
	bandit.brain.active = false
	await frames(60)
	check("rock_blocks_his_view", bandit.get_target() == null)
	await place(spot + Vector3(0, 0, 9), spot, Vector3(0, 0, 1), true)
	check("sees_the_hero_in_front", await wait_until(func(): return bandit.get_target() == player, 30))
	await frames(20)
	check("pauses_before_charging", bandit.get_horizontal_speed() < 0.3, "v=%.2f" % bandit.get_horizontal_speed())
	await frames(60)
	check("runs_at_the_hero", bandit.get_horizontal_speed() > 3.5, "v=%.2f" % bandit.get_horizontal_speed())

	# --- Walks around the rock ------------------------------------------------------
	await place(Vector3(-6, 0, -7.5), Vector3(-6, 0, -0.5), Vector3(0, 0, -1), true)
	bandit.perception.alert(player)
	bandit.perception.memory_time = 30.0
	var reached: bool = await wait_until(func(): return bandit.distance_to(player.global_position) < 3.6, 420)
	check("walks_around_the_rock", reached, "d=%.1f" % bandit.distance_to(player.global_position))
	bandit.perception.memory_time = 5.0

	# --- Each attack: reaches the hero, never passes through him -----------------------
	for combo in [[slash], [backslash], [chop], [slash, backslash]]:
		var id: String = "+".join(combo.map(func(a): return String(a.id)))
		for distance in [1.3, 1.8, 2.3]:
			await place(Vector3.ZERO + spot, spot + Vector3(0, 0, distance), Vector3(0, 0, -1), false)
			var r: Dictionary = await swing(combo)
			check("%s_hits_at_%.1fm" % [id, distance], r["damage"] >= combo[0].damage, "damage=%.0f" % r["damage"])
			check("%s_never_inside_at_%.1fm" % [id, distance], r["closest"] > BLADE_RADIUS - 0.03,
					"closest %.3f m (%s)" % [r["closest"], r["worst"]])
		await place(spot, spot + Vector3(0, 0, 4.2), Vector3(0, 0, -1), false)
		var far: Dictionary = await swing(combo)
		check("%s_misses_out_of_reach" % id, is_zero_approx(far["damage"]))

	# --- The hero steps aside after he has committed ----------------------------------
	await place(spot, spot + Vector3(0, 0, 1.9), Vector3(0, 0, -1), false)
	bandit.perception.alert(player)
	combat.start_attack([chop] as Array[AttackData])
	await wait_until(func(): return combat.state == S.WINDUP and not combat.can_turn(), 120)
	player.global_position += Vector3(1.5, 0, 0)
	await wait_until(func(): return combat.state == S.IDLE, 200)
	check("chop_can_be_sidestepped", is_equal_approx(player.health.current_health, player.health.max_health))

	# --- Rolling through the blade -----------------------------------------------------
	await place(spot, spot + Vector3(0, 0, 1.8), Vector3(0, 0, -1), false)
	combat.start_attack([slash] as Array[AttackData])
	await wait_until(func(): return combat.state == S.ACTIVE, 120)
	player.health.invulnerable = true
	await wait_until(func(): return combat.state != S.ACTIVE, 60)
	player.health.invulnerable = false
	check("roll_iframes_avoid_the_blow", is_equal_approx(player.health.current_health, player.health.max_health))
	check("blade_flies_on_after_a_roll", bandit.get_node("%WeaponPivot").rotation_degrees.distance_to(slash.strike_pose) < 40.0 \
			or combat.state == S.RECOVERY and hero_clearance() < 5.0)

	# --- Block ---------------------------------------------------------------------------
	await place(spot, spot + Vector3(0, 0, 1.8), Vector3(0, 0, -1), false)
	Input.action_press(&"block")
	await frames(3)
	var typed: Array[AttackData] = [slash, backslash]
	combat.start_attack(typed)
	var recoiled: bool = await wait_until(func(): return combat.state == S.RECOIL, 120)
	check("block_throws_him_back", recoiled)
	check("block_stops_most_damage", player.health.current_health > 146.0 and player.health.current_health < 150.0,
			"hp=%.1f" % player.health.current_health)
	check("block_costs_stamina", player.stamina.current_stamina < 85.0, "st=%.0f" % player.stamina.current_stamina)
	await frames(12)
	check("open_after_a_block", combat.is_stunned())
	await frames(14)
	check("held_block_opens_him_only_briefly", not combat.is_stunned())
	await wait_until(func(): return combat.state == S.IDLE, 120)
	check("combo_ends_on_a_block", player.health.current_health > 146.0)
	Input.action_release(&"block")

	# --- Flinch, poise, stagger -------------------------------------------------------------
	await place(spot, spot + Vector3(0, 0, 1.8), Vector3(0, 0, -1), false)
	hit_on(bandit, player, 18.0, Vector3.ZERO, 12.0)
	check("light_hit_flinches", combat.state == S.FLINCH and is_equal_approx(bandit.health.current_health, 102.0))
	check("being_hit_alerts_him", bandit.get_target() == player)
	hit_on(bandit, player, 20.0, Vector3.ZERO, 12.0)
	check("two_light_hits_do_not_stagger", combat.state != S.STAGGER)
	hit_on(bandit, player, 28.0, Vector3.ZERO, 16.0)
	check("third_light_hit_staggers", combat.state == S.STAGGER)
	await place(spot, spot + Vector3(0, 0, 1.8), Vector3(0, 0, -1), false)
	combat.start_attack([slash] as Array[AttackData])
	await frames(10)
	hit_on(bandit, player, 18.0)
	check("light_hit_does_not_stop_his_swing", combat.state == S.WINDUP)
	hit_on(bandit, player, 45.0)
	check("heavy_hit_stops_his_swing", combat.state == S.STAGGER and not bandit.get_node("%Hitbox").is_active())
	await place(spot, spot + Vector3(0, 0, 1.6), Vector3(0, 0, -1), true)
	hit_on(bandit, player, 45.0)
	var stagger_distance: float = bandit.distance_to(player.global_position)
	await wait_until(func(): return combat.state == S.IDLE, 120)
	await frames(35)
	check("jumps_clear_after_a_stagger", bandit.distance_to(player.global_position) > stagger_distance + 0.6,
			"%.2f -> %.2f" % [stagger_distance, bandit.distance_to(player.global_position)])

	# --- The hero's real sword hits him ---------------------------------------------------------
	await place(spot, spot + Vector3(0, 0, 1.7), Vector3(0, 0, -1), false)
	player.combat.request_attack(&"heavy")
	await wait_until(func(): return bandit.health.current_health < 120.0, 120)
	check("hero_tapped_heavy_only_flinches", is_equal_approx(bandit.health.current_health, 75.0) and combat.state == S.FLINCH,
			"hp=%.0f" % bandit.health.current_health)
	await place(spot, spot + Vector3(0, 0, 1.7), Vector3(0, 0, -1), false)
	Input.action_press(&"attack_heavy")
	player.combat.request_attack(&"heavy")
	await wait_until(func(): return bandit.health.current_health < 120.0, 180)
	Input.action_release(&"attack_heavy")
	check("hero_charged_heavy_staggers", is_equal_approx(bandit.health.current_health, 48.0) and combat.state == S.STAGGER,
			"hp=%.0f" % bandit.health.current_health)
	await frames(2)
	check("health_bar_shows", bandit.get_node("HealthBar").visible)
	await frames(60)

	# --- Death and return ------------------------------------------------------------------------
	await place(spot, spot + Vector3(0, 0, 1.8), Vector3(0, 0, -1), true)
	player.lock_on._set_target(bandit)
	var killed: Array = [0]
	root.get_node("Events").enemy_killed.connect(func(_e): killed[0] += 1)
	hit_on(bandit, player, 500.0, Vector3(0, 0, 4))
	await frames(60)
	check("dies_once", killed[0] == 1 and bandit.is_dead() and combat.state == S.DEAD)
	check("body_lies_on_the_ground", bandit.body_motion.is_collapsed() and absf(bandit.body_motion.basis.y.y) < 0.05)
	check("falls_away_from_the_blow", bandit.body_motion.global_basis.y.z > 0.9, "%s" % bandit.body_motion.global_basis.y)
	check("lock_on_released", not player.lock_on.is_locked())
	check("corpse_cannot_be_hit", not hit_on(bandit, player, 10.0))
	check("health_bar_hidden_when_dead", not bandit.get_node("HealthBar").visible)
	bandit.home = Transform3D(bandit.global_basis, spot + Vector3(0, 0, 14))
	await wait_until(func(): return not bandit.is_dead(), 60 * 12)
	await frames(5)
	check("comes_back_at_his_post", bandit.visible and not bandit.is_dead() and bandit.distance_to(bandit.home.origin) < 0.5 \
			and bandit.is_in_group(&"lock_on_target") and bandit.brain.active)

	# --- Free fight: the hero just stands there -----------------------------------------------------
	player.health.max_health = 100000.0
	await place(spot, spot + Vector3(0, 0, 7), Vector3(0, 0, -1), true)
	var seen: Dictionary = {}
	var on_start = func(attack): seen[attack.id] = seen.get(attack.id, 0) + 1
	combat.attack_started.connect(on_start)
	var landed: Array = [0]
	combat.attack_landed.connect(func(_t, _h): landed[0] += 1)
	var worst_clearance: float = INF
	var worst_info: String = ""
	var farthest: float = 0.0
	for i in 60 * 60:
		await physics_frame
		var c: float = hero_clearance()
		if c < worst_clearance:
			worst_clearance = c
			worst_info = "f%d %s t=%.2f d=%.2f %s" % [i, S.keys()[combat.state], combat._state_time, bandit.distance_to(player.global_position), combat.current_attack.id if combat.current_attack else &""]
		if i > 240:
			farthest = maxf(farthest, bandit.distance_to(player.global_position))
	check("uses_every_attack", seen.size() == 3, str(seen))
	check("keeps_the_pressure_up", landed[0] >= 10 and landed[0] <= 45, "%d hits in 60 s" % landed[0])
	check("stays_near_the_fight", farthest < 7.0, "farthest %.1f m" % farthest)
	check("weapon_never_inside_the_hero", worst_clearance > BLADE_RADIUS - 0.03, "closest %.3f m (%s)" % [worst_clearance, worst_info])

	# --- He loses interest once the hero is dead ----------------------------------------------------
	player.health.max_health = 150.0
	await place(spot, spot + Vector3(0, 0, 6), Vector3(0, 0, -1), true)
	await wait_until(func(): return bandit.distance_to(player.global_position) < 3.0, 300)
	player.health.take_damage(1000.0)
	await frames(60)
	check("hero_falls", player.body_motion.is_collapsed())
	check("death_screen", main.get_node("UI/HUD/DeathScreen").visible)
	check("forgets_a_dead_hero", bandit.get_target() == null)
	await wait_until(func(): return bandit.distance_to(bandit.home.origin) < 0.7, 900)
	check("walks_back_to_his_post", bandit.distance_to(bandit.home.origin) < 0.7, "%.1f m" % bandit.distance_to(bandit.home.origin))

	# --- Lock-on camera: beside the hero, but "forward" still leads to the target ---------------------
	await place(spot, spot + Vector3(0, 0, 3), Vector3(0, 0, -1), false)
	player.body_motion.stand_up()
	player.lock_on._set_target(bandit)
	await frames(90)
	var to_bandit: Vector3 = (bandit.global_position - player.global_position).normalized()
	check("forward_leads_to_the_target", player.camera.get_flat_forward().dot(to_bandit) > 0.99)
	var view: Vector3 = -root.get_camera_3d().global_basis.z
	view.y = 0.0
	check("camera_looks_past_the_shoulder", rad_to_deg(view.normalized().angle_to(to_bandit)) > 20.0)

	# --- The arena restarts after the hero dies ------------------------------------------------------
	main.queue_free()
	await frames(3)
	change_scene_to_file("res://scenes/world/main.tscn")
	await wait_until(func(): return current_scene != null, 60)
	await frames(20)
	var first_scene: int = current_scene.get_instance_id()
	current_scene.get_node("Player").health.take_damage(1000.0)
	await frames(60)
	check("waits_before_the_restart", current_scene != null and current_scene.get_instance_id() == first_scene)
	await wait_until(func(): return current_scene != null and current_scene.get_instance_id() != first_scene, 400)
	await frames(30)
	check("restarts_with_a_living_hero", current_scene.get_instance_id() != first_scene \
			and not current_scene.get_node("Player").health.is_dead() \
			and not current_scene.get_node("UI/HUD/DeathScreen").visible)

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
