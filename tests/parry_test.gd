extends SceneTree
## Checks the timed block (parry) and the counter attack against the bandit's
## real sword: timing, mashing, cost, openings, and that no blade cuts through. Run:
##   godot --headless --path . --fixed-fps 60 --script res://tests/parry_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const SPOT: Vector3 = Vector3(8, 0, 8)

var main
var player
var hero
var bandit
var enemy
var fails: int = 0
var parries: int = 0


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


func hold_block(held: bool) -> void:
	if held:
		Input.action_press(&"block")
	else:
		Input.action_release(&"block")


func hero_blade_clearance() -> float:
	return clearance(player.get_node("%Hitbox"), bandit)


func clearance(hitbox, body) -> float:
	var seg: PackedVector3Array = hitbox.get_blade_segment()
	var core: PackedVector3Array = body.get_node("%Hurtbox").get_core_segment()
	var radius: float = body.get_node("%Hurtbox").get_surface_radius()
	var best: float = INF
	for i in 41:
		var p: Vector3 = seg[0].lerp(seg[1], float(i) / 40.0)
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, core[0], core[1])) - radius)
	return best


## Frames from the start of `attack` until it touches the hero, measured without a guard.
func frames_to_contact(attack, distance: float) -> int:
	await place(distance)
	enemy.start_attack([attack] as Array[AttackData])
	var n: int = 0
	while player.health.current_health >= 150.0 and n < 200:
		await physics_frame
		n += 1
	return n


## Presses block `lead` frames before contact and reports what the blow did.
func block_with_lead(attack, contact: int, lead: int, release_after: int = -1) -> Dictionary:
	await place(1.8)
	await frames(40)  # forget earlier presses
	parries = 0
	enemy.start_attack([attack] as Array[AttackData])
	await frames(contact - lead)
	hold_block(true)
	if release_after >= 0:
		await frames(release_after)
		hold_block(false)
	await wait_until(func(): return enemy.state != enemy.State.WINDUP and enemy.state != enemy.State.ACTIVE, 200)
	return {"parried": parries == 1, "hp": player.health.current_health,
			"stamina": player.stamina.current_stamina, "state": enemy.State.keys()[enemy.state]}


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	hero = player.combat
	bandit = main.get_node("Enemies/Bandit")
	enemy = bandit.combat
	for dummy in main.get_node("Dummies").get_children():
		dummy.global_position += Vector3(-15, 0, -8)
	hero.hit_parried.connect(func(_h): parries += 1)
	var S = hero.State
	var ES = enemy.State
	var path: String = "res://scenes/enemies/bandit/attacks/%s.tres"

	# --- Every attack of the bandit can be parried, early and late in the window ------
	for id: String in ["slash", "backslash", "chop"]:
		var attack = load(path % id)
		var contact: int = await frames_to_contact(attack, 1.8)
		for lead: int in [4, 9]:
			var r: Dictionary = await block_with_lead(attack, contact, lead)
			check("%s_parried_%d_frames_before" % [id, lead], r["parried"] and is_equal_approx(r["hp"], 150.0)
					and is_equal_approx(r["stamina"], 100.0) and r["state"] == "RECOIL", str(r))
			hold_block(false)
		var early: Dictionary = await block_with_lead(attack, contact, 18)
		check("%s_early_press_only_blocks" % id, not early["parried"] and early["hp"] < 150.0 and early["hp"] > 140.0
				and early["stamina"] < 90.0, str(early))
		hold_block(false)

	var slash = load(path % "slash")
	var slash_contact: int = await frames_to_contact(slash, 1.8)
	var tapped: Dictionary = await block_with_lead(slash, slash_contact, 8, 2)
	check("quick_tap_parries_too", tapped["parried"], str(tapped))
	await frames(20)
	check("guard_drops_after_a_tap", not hero.is_blocking())

	# --- Mashing does not work ------------------------------------------------------------
	await place(6.0)
	await frames(40)
	var windows: Array = []
	for i in 4:
		hold_block(true)
		await frames(2)
		windows.append(hero._current_parry_window)
		hold_block(false)
		await frames(4)
	check("mashing_shrinks_the_window", is_equal_approx(windows[0], 0.2) and is_equal_approx(windows[1], 0.1)
			and is_equal_approx(windows[3], 0.07), str(windows))
	await frames(40)
	hold_block(true)
	await frames(2)
	check("window_recovers_after_a_pause", is_equal_approx(hero._current_parry_window, 0.2))
	hold_block(false)

	# --- From behind there is no parry ------------------------------------------------------
	await place(1.8)
	await frames(40)
	player.visual.rotation.y = 0.0
	parries = 0
	hold_block(true)
	await frames(2)
	var hit := HitData.new()
	hit.attacker = bandit
	hit.damage = 18.0
	hit.poise_damage = 18.0
	player.get_node("%Hurtbox").receive_hit(hit)
	check("no_parry_from_behind", parries == 0 and is_equal_approx(player.health.current_health, 132.0))
	hold_block(false)

	# --- Openings and the counter --------------------------------------------------------------
	for id: String in ["slash", "backslash", "chop"]:
		var attack = load(path % id)
		var contact: int = await frames_to_contact(attack, 1.5)
		var hero_steel: float = INF
		await block_with_lead(attack, contact, 6)
		for i in 30:
			hero_steel = minf(hero_steel, hero_blade_clearance())
			await physics_frame
		check("%s_guard_stays_out_of_his_body" % id, hero_steel > 0.015, "closest %.3f m, gap %.2f" % [hero_steel, bandit.distance_to(player.global_position)])
		hold_block(false)

	await block_with_lead(slash, slash_contact, 6)
	await frames(2)
	check("blade_glints_while_counter_is_open", hero._sword_material.emission_energy_multiplier > 1.0)
	await frames(64)
	check("parried_bandit_stays_open", enemy.state == ES.RECOIL)
	check("counter_expires", not hero.can_counter() and hero._sword_material.emission_energy_multiplier < 0.01)
	hold_block(false)

	for id: String in ["slash", "chop"]:
		var attack = load(path % id)
		var contact: int = await frames_to_contact(attack, 1.8)
		await block_with_lead(attack, contact, 6)
		await tap(&"attack_light")
		await wait_until(func(): return hero.is_attacking(), 30)
		check("%s_light_becomes_the_counter" % id, hero.current_attack != null and hero.current_attack.id == &"counter")
		var closest: float = INF
		var worst: String = ""
		var staggered: bool = false
		for i in 60:
			await physics_frame
			staggered = staggered or enemy.state == ES.STAGGER
			var c: float = hero_blade_clearance()
			if c < closest:
				closest = c
				worst = "f%d %s" % [i, S.keys()[hero.state]]
		check("%s_counter_hits_and_staggers" % id, is_equal_approx(bandit.health.current_health, 86.0) and staggered,
				"hp=%.0f" % bandit.health.current_health)
		check("%s_counter_never_cuts_through" % id, closest > 0.015, "closest %.3f m (%s)" % [closest, worst])
		hold_block(false)
		await wait_until(func(): return hero.state == S.IDLE)
		check("%s_counter_is_used_up" % id, not hero.can_counter())

	await block_with_lead(slash, slash_contact, 6)
	hold_block(false)
	await tap(&"attack_light")
	await wait_until(func(): return bandit.health.current_health < 120.0, 90)
	await tap(&"attack_light")
	await wait_until(func(): return hero.state == S.WINDUP, 60)
	check("counter_flows_into_the_finisher", hero.current_attack.id == &"light_3")
	await wait_until(func(): return hero.state == S.IDLE)

	await place(6.0)
	hero.request_attack(&"light")
	await frames(2)
	check("plain_light_without_a_parry", hero.current_attack.id == &"light_1")

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
