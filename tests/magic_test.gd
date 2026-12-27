extends SceneTree
## Checks mana and the fire wave: cost, regeneration, who burns and when, walls,
## what can interrupt a cast, and how it fits in with the sword. Run:
##   godot --headless --path . --fixed-fps 60 --script res://tests/magic_test.gd
## Objects are left untyped on purpose: --script compiles before autoloads exist.

@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access")

const SPOT: Vector3 = Vector3(8, 0, 8)

var main
var player
var hero
var spells
var bandits: Array = []
var fails: int = 0


func _initialize() -> void:
	seed(11)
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


func get_wave():
	var waves: Array = root.find_children("*", "Node3D", true, false).filter(func(n): return n.has_method("get_travelled"))
	return waves[-1] if not waves.is_empty() else null


## Hero on the spot looking along +Z with full bars; the bandits at `places`
## (relative to him), awake or not, the rest far away.
func place(places: Array, spot: Vector3 = SPOT) -> void:
	await wait_until(func(): return hero.state == hero.State.IDLE and not player.is_dodging() and not player.is_recovering())
	await wait_until(func(): return get_wave() == null)
	Engine.time_scale = 1.0
	player.global_position = spot
	player.velocity = Vector3.ZERO
	player.knockback.clear()
	player.visual.rotation.y = PI
	player.camera._yaw = PI
	player.stamina.current_stamina = player.stamina.max_stamina
	player.mana.current_mana = player.mana.max_mana
	player.health.revive()
	for i in bandits.size():
		var bandit = bandits[i]
		if bandit.health.is_dead():
			bandit._respawn()
		bandit.brain.active = false
		bandit.perception.set_physics_process(false)
		bandit.combat.reset()
		bandit.global_position = spot + places[i] if i < places.size() else Vector3(-20, 0, 15 + i * 2)
		bandit.velocity = Vector3.ZERO
		bandit.knockback.clear()
		bandit.health.revive()
		bandit.visual.rotation.y = -bandit.global_rotation.y
	await frames(3)


func hurt(bandit) -> float:
	return bandit.health.max_health - bandit.health.current_health


## Casts and follows the wave until it is gone.
func cast() -> void:
	await tap(&"cast_spell")
	await wait_until(func(): return get_wave() != null, 90)
	await wait_until(func(): return get_wave() == null or not get_wave().is_burning(), 120)


func strike(damage: float) -> void:
	var hit := HitData.new()
	hit.attacker = bandits[0]
	hit.damage = damage
	hit.poise_damage = damage
	player.get_node("%Hurtbox").receive_hit(hit)


func _run() -> void:
	await frames(20)
	player = main.get_node("Player")
	hero = player.combat
	spells = player.spells
	bandits = main.get_node("Enemies").get_children()
	for bandit in bandits:
		bandit.corpse_time = 1000.0
	for dummy in main.get_node("Dummies").get_children():
		dummy.global_position += Vector3(-15, 0, -8)
	var S = hero.State
	var spell = spells.spell
	var mana = player.mana
	var hud = main.get_node("UI/HUD")

	# --- Mana ----------------------------------------------------------------------------
	await place([])
	check("starts_full", is_equal_approx(mana.current_mana, 100.0) and is_equal_approx(hud.mana_bar.value, 100.0))
	await tap(&"cast_spell")
	check("cast_begins", hero.is_casting() and spells.is_gathering())
	await frames(15)
	check("not_paid_while_gathering", is_equal_approx(mana.current_mana, 100.0))
	check("hand_glows", spells.hand_effect.visible and spells.hand_light.light_energy > 0.3)
	await wait_until(func(): return get_wave() != null, 60)
	check("paid_at_release", is_equal_approx(mana.current_mana, 60.0), "%.1f" % mana.current_mana)
	await wait_until(func(): return hero.state == S.IDLE, 60)
	check("hand_goes_dark", await wait_until(func(): return not spells.hand_effect.visible, 30))
	check("bar_shows_it", hud.mana_bar.value < 65.0)
	await frames(60)
	var before: float = mana.current_mana
	await frames(60)
	check("comes_back_slowly", absf(mana.current_mana - before - 5.0) < 0.3, "%.2f in 1 s" % (mana.current_mana - before))
	await wait_until(func(): return get_wave() == null)
	mana.current_mana = 39.0
	await tap(&"cast_spell")
	await frames(2)
	check("refused_without_mana", hero.state == S.IDLE and get_wave() == null and mana.current_mana < 40.0)
	check("player_is_told", hud.mana_warning.modulate.a > 0.9)
	await frames(80)
	check("warning_goes_away", hud.mana_warning.modulate.a < 0.05)

	# --- Who burns --------------------------------------------------------------------------
	await place([Vector3(0, 0, 3), Vector3(2.2, 0, 4.5), Vector3(-2.6, 0, 5.2), Vector3(0, 0, -2)])
	await cast()
	check("burns_everyone_in_the_fan", hurt(bandits[0]) == 30.0 and hurt(bandits[1]) == 30.0 and hurt(bandits[2]) == 30.0,
			"%.0f %.0f %.0f" % [hurt(bandits[0]), hurt(bandits[1]), hurt(bandits[2])])
	check("not_behind_the_hero", hurt(bandits[3]) == 0.0)
	check("does_not_hurt_the_hero", is_equal_approx(player.health.current_health, 150.0))
	await place([Vector3(0, 0, 8.2), Vector3(5, 0, 3)])
	await cast()
	check("not_beyond_its_reach", hurt(bandits[0]) == 0.0)
	check("not_beside_the_fan", hurt(bandits[1]) == 0.0)
	await place([Vector3(0, 0, 0.9)])
	await cast()
	check("burns_one_who_stands_close", hurt(bandits[0]) == 30.0)

	# --- Only the visible fire burns, the moment it arrives ------------------------------------
	for distance: float in [2.0, 4.0, 6.5]:
		await place([Vector3(0, 0, distance)])
		await tap(&"cast_spell")
		await wait_until(func(): return hurt(bandits[0]) > 0.0, 150)
		var wave = get_wave()
		var gap: float = distance - bandits[0].hurtbox.get_surface_radius() - (wave.get_travelled() if wave != null else 0.0)
		check("%.1fm_burns_on_touch" % distance, wave != null and gap < 0.2 and gap > -0.35, "gap %.2f" % gap)
		await wait_until(func(): return get_wave() == null)
		check("%.1fm_burns_once" % distance, hurt(bandits[0]) == 30.0)

	# --- Walls --------------------------------------------------------------------------------------
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	wall_shape.shape = BoxShape3D.new()
	wall_shape.shape.size = Vector3(1.6, 3, 0.3)
	wall.add_child(wall_shape)
	main.add_child(wall)
	wall.global_position = SPOT + Vector3(0, 1.5, 2)
	await place([Vector3(0, 0, 4), Vector3(2.4, 0, 4.2)])
	await cast()
	check("wall_shelters", hurt(bandits[0]) == 0.0)
	check("goes_on_past_the_wall", hurt(bandits[1]) == 30.0)
	wall_shape.shape.size = Vector3(8, 3, 0.3)
	wall.global_position = SPOT + Vector3(0, 1.5, 0.8)
	await place([Vector3(0, 0, 2)])
	await tap(&"cast_spell")
	await wait_until(func(): return get_wave() != null, 90)
	await frames(12)
	check("dies_out_at_a_long_wall", not get_wave().is_burning() and hurt(bandits[0]) == 0.0)
	# A raised floor carries it along.
	wall_shape.shape.size = Vector3(20, 0.4, 20)
	wall.global_position = SPOT + Vector3(0, 0.2, 13.0)
	await place([Vector3(0, 0.4, 5)])
	await cast()
	check("climbs_a_step", hurt(bandits[0]) == 30.0)
	wall.free()

	# --- Balance: fire first, sword after ------------------------------------------------------------
	await place([Vector3(0, 0, 1.8)])
	var ES = bandits[0].combat.State
	await cast()
	check("fire_alone_does_not_stagger", bandits[0].combat.state != ES.STAGGER and is_equal_approx(bandits[0].combat.poise, 10.0))
	await frames(30)
	check("fire_pushes_back", bandits[0].distance_to(player.global_position) > 2.3, "%.2f m" % bandits[0].distance_to(player.global_position))
	bandits[0].combat.take_poise_damage(12.0)
	check("fire_and_a_light_blow_stagger", bandits[0].combat.state == ES.STAGGER)
	await place([Vector3(0, 0, 3)])
	bandits[0].health.current_health = 20.0
	await cast()
	check("fire_kills", bandits[0].health.is_dead())
	check("he_falls_away_from_the_fire", bandits[0].knockback.velocity.z >= 0.0)

	# --- Aim -------------------------------------------------------------------------------------------
	await place([Vector3(3.5, 0, 0.5)])
	player.lock_on._set_target(bandits[0])
	await cast()
	player.lock_on.release()
	check("turns_to_the_locked_enemy", hurt(bandits[0]) == 30.0)
	await place([Vector3(0, 0, 4)])
	player.visual.rotation.y = PI + deg_to_rad(80.0)
	await cast()
	check("goes_where_the_camera_looks", hurt(bandits[0]) == 30.0)

	# --- Being hit while casting ---------------------------------------------------------------------------
	await place([Vector3(0, 0, 4)])
	await tap(&"cast_spell")
	await frames(12)
	strike(10.0)
	check("a_blow_spoils_it", hero.state == S.STAGGER and not spells.is_casting())
	await frames(60)
	check("spoiled_cast_costs_nothing", get_wave() == null and hurt(bandits[0]) == 0.0 and is_equal_approx(mana.current_mana, 100.0))
	await place([])
	await tap(&"cast_spell")
	await frames(6)
	player.health.take_damage(1000.0)
	await frames(60)
	check("the_dead_do_not_cast", get_wave() == null and not spells.is_casting())
	player.body_motion.stand_up()

	# --- Together with rolls, blocks and the sword --------------------------------------------------------------
	await place([])
	await tap(&"cast_spell")
	await tap(&"dodge")
	await frames(3)
	check("no_roll_while_gathering", hero.is_casting() and not player.is_dodging())
	await wait_until(func(): return get_wave() != null, 90)
	await frames(2)
	await tap(&"dodge")
	check("roll_waits_for_recovery", not player.is_dodging())
	check("then_he_rolls", await wait_until(func(): return player.is_dodging(), 20) and hero.state == S.IDLE and not spells.is_casting())
	await place([])
	Input.action_press(&"block")
	await tap(&"cast_spell")
	await frames(5)
	check("guard_is_down_while_casting", hero.is_casting() and not hero.is_blocking())
	Input.action_release(&"block")
	await place([])
	await tap(&"attack_light")
	await frames(3)
	check("swing_first", hero.is_attacking())
	await wait_until(func(): return hero.state == S.RECOVERY, 90)
	await tap(&"cast_spell")
	check("spell_waits_for_the_swing", not hero.is_casting())
	check("then_the_spell", await wait_until(func(): return hero.is_casting(), 60))
	await wait_until(func(): return get_wave() != null, 90)
	await frames(12)
	await tap(&"attack_light")
	check("then_the_sword_again", await wait_until(func(): return hero.is_attacking(), 40) and not spells.is_casting())
	await place([])
	await frames(30)
	check("sword_back_at_rest", hero.sword_pivot.rotation_degrees.distance_to(hero.rest_pose) < 1.0, str(hero.sword_pivot.rotation_degrees))

	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
