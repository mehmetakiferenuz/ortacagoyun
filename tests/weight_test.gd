extends SceneTree
## Checks the weight of the sword: swings that hold through small blows, balance
## damage, the delayed roll and the bandit's earlier warning glint. Run:
##   godot --headless --path . --fixed-fps 60 --script res://tests/weight_test.gd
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


## A blow like the bandit's, straight from the front.
func strike_hero(damage: float) -> void:
	var hit := HitData.new()
	hit.attacker = bandit
	hit.damage = damage
	hit.poise_damage = damage
	hit.knockback = Vector3(0, 0, -3)
	player.get_node("%Hurtbox").receive_hit(hit)


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	hero = player.combat
	bandit = main.get_node("Enemies/Bandit")
	enemy = bandit.combat
	for dummy in main.get_node("Dummies").get_children():
		dummy.global_position += Vector3(-15, 0, -8)
	var S = hero.State
	var shrugged: Array = [0]
	hero.hit_shrugged_off.connect(func(_h): shrugged[0] += 1)

	# --- Heavy swing holds through small blows ------------------------------------
	await place(6.0)
	hero.request_attack(&"heavy")
	await wait_until(func(): return hero.state == S.WINDUP)
	await frames(6)
	strike_hero(18.0)
	check("early_windup_is_open", hero.state == S.STAGGER)

	await place(6.0)
	hero.request_attack(&"heavy")
	await wait_until(func(): return hero.is_armored())
	check("armor_starts_half_way", hero.state == S.WINDUP and absf(hero._state_time - 0.325) < 0.03, "t=%.2f" % hero._state_time)
	strike_hero(18.0)
	check("heavy_holds_through_a_small_blow", hero.state == S.WINDUP and shrugged[0] == 1)
	check("small_blow_still_hurts", is_equal_approx(player.health.current_health, 132.0), "hp=%.0f" % player.health.current_health)
	check("heavy_swing_completes", await wait_until(func(): return hero.state == S.ACTIVE, 60))
	await wait_until(func(): return hero.state == S.RECOVERY)
	strike_hero(18.0)
	check("recovery_is_open", hero.state == S.STAGGER)

	await place(6.0)
	hero.request_attack(&"heavy")
	await wait_until(func(): return hero.is_armored())
	strike_hero(32.0)
	check("heavy_blow_stops_it", hero.state == S.STAGGER)

	await place(6.0)
	player.health.take_damage(140.0)
	hero.request_attack(&"heavy")
	await wait_until(func(): return hero.is_armored())
	strike_hero(18.0)
	check("armor_does_not_prevent_death", player.health.is_dead() and not hero.is_attacking())
	player.body_motion.stand_up()
	player.health.revive()

	await place(6.0)
	hero.request_attack(&"light")
	await wait_until(func(): return hero.state == S.ACTIVE)
	strike_hero(16.0)
	check("first_light_does_not_hold", hero.state == S.STAGGER)

	await place(6.0)
	hero._start_attack(hero.light_combo[2])
	await wait_until(func(): return hero.state == S.ACTIVE)
	strike_hero(18.0)
	check("combo_finisher_holds", hero.state == S.ACTIVE)

	# --- The bandit's real slash against a charging hero ----------------------------
	await place(1.8)
	Input.action_press(&"attack_heavy")
	hero.request_attack(&"heavy")
	await frames(12)
	enemy.start_attack([load("res://scenes/enemies/bandit/attacks/slash.tres")] as Array[AttackData])
	await wait_until(func(): return player.health.current_health < 150.0, 90)
	check("real_slash_lands_on_the_hero", is_equal_approx(player.health.current_health, 132.0), "hp=%.0f" % player.health.current_health)
	check("charge_survives_the_slash", hero.is_attacking(), "state=%s" % S.keys()[hero.state])
	await wait_until(func(): return bandit.health.current_health < 120.0, 120)
	Input.action_release(&"attack_heavy")
	check("answer_staggers_the_bandit", enemy.state == enemy.State.STAGGER, "hp=%.0f" % bandit.health.current_health)

	# --- Balance damage with the real sword -------------------------------------------
	await place(1.7)
	hero.request_attack(&"heavy")
	await wait_until(func(): return bandit.health.current_health < 120.0)
	check("tapped_heavy_does_not_stagger", enemy.state == enemy.State.FLINCH)
	check("tapped_heavy_leaves_him_shaken", is_equal_approx(enemy.poise, 12.0), "poise=%.1f" % enemy.poise)
	# The heavy blow throws him out of reach: step after him, then cut.
	await wait_until(func(): return hero.state == S.IDLE)
	var gap: float = bandit.distance_to(player.global_position)
	Input.action_press(&"move_forward")
	player.lock_on._set_target(bandit)
	var caught_up: bool = await wait_until(func(): return bandit.distance_to(player.global_position) < 1.9, 120)
	Input.action_release(&"move_forward")
	hero.request_attack(&"light")
	await wait_until(func(): return bandit.health.current_health < 75.0, 90)
	check("heavy_then_light_staggers", enemy.state == enemy.State.STAGGER,
			"gap=%.2f caught_up=%s hp=%.0f" % [gap, caught_up, bandit.health.current_health])
	player.lock_on.release()

	await place(1.7)
	for i in 3:
		var before: float = bandit.health.current_health
		hero.request_attack(&"light")
		await wait_until(func(): return bandit.health.current_health < before)
		check("combo_hit_%d" % (i + 1), (enemy.state == enemy.State.STAGGER) == (i == 2), "poise=%.0f" % enemy.poise)

	# --- Rolling out of a swing costs a moment -------------------------------------------
	for kind: StringName in [&"light", &"heavy"]:
		await place(6.0)
		hero.request_attack(kind)
		await wait_until(func(): return hero.state == S.RECOVERY)
		var wait_time: float = hero.current_attack.dodge_cancel_time
		var waited: Array = [0]
		await tap(&"dodge")
		waited[0] = 2
		while not player.is_dodging() and waited[0] < 60:
			await physics_frame
			waited[0] += 1
		check("%s_roll_waits" % kind, absf(waited[0] / 60.0 - wait_time) < 0.06, "%.2f s, wanted %.2f" % [waited[0] / 60.0, wait_time])
		await frames(50)
	await place(6.0)
	hero.request_attack(&"heavy")
	await frames(6)
	await tap(&"dodge")
	await frames(30)
	check("roll_pressed_too_early_is_forgotten", not player.is_dodging() and hero.is_attacking())

	# --- The bandit's warning ------------------------------------------------------------
	await place(6.0)
	enemy.start_attack([load("res://scenes/enemies/bandit/attacks/backslash.tres")] as Array[AttackData])
	var lit: int = 0
	while enemy.state != enemy.State.ACTIVE:
		await physics_frame
		if enemy.state == enemy.State.WINDUP and enemy._blade_material.emission_energy_multiplier > 0.3:
			lit += 1
	check("glint_leaves_time_to_react", lit / 60.0 > 0.34, "visible %.2f s before the blow" % (lit / 60.0))

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
